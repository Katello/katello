import React from 'react';
import { translate as __ } from 'foremanReact/common/I18n';
import { Grid, GridItem, Content, ContentVariants } from '@patternfly/react-core';
import ContentViewsTable from './Table/ContentViewsTable';
import ContentViewsCounter from './components/ContentViewsCounter';

const ContentViewsPage = () => (
  <>
    <Grid className="margin-24">
      <GridItem span={12}>
        <Content ouiaId="cvPageHeaderText" component={ContentVariants.h1}>{__('Content views')}</Content>
      </GridItem>
      <GridItem span={12} className="margin-top-8">
        <ContentViewsCounter />
      </GridItem>
    </Grid>
    <Grid>
      <GridItem span={12}>
        <ContentViewsTable />
      </GridItem>
    </Grid>
  </>
);

export default ContentViewsPage;
